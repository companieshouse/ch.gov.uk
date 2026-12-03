use CH::Perl;
use CH::Test;
use Test::More;
use Mojo::Util qw(monkey_patch);

my $class = 'ChGovUk::Controllers::StaticPages';
use_ok $class;

{
    package Local::StaticPagesApp;
    sub log { return $_[0] }
    sub info { return }
}

my ($filepath, $rendered, $not_found, $stashed);
monkey_patch $class,
    param => sub { return $filepath },
    app => sub { return bless {}, 'Local::StaticPagesApp' },
    stash => sub {
        my ($self, %values) = @_;
        $stashed = \%values;
        return $self;
    },
    render => sub {
        my ($self, %options) = @_;
        $rendered = \%options;
        return 1;
    },
    render_not_found => sub { $not_found++; return 1 };

my $controller = bless {}, $class;
for my $page (qw(
    accessibility-statement
    contact-us
    cookies
    corporate-officer-identification-type
    feedback
    guidance
    other-filings
    registered-office-address-undeliverable
    replaced-address-help
)) {
    $filepath = $page;
    ($rendered, $not_found, $stashed) = (undef, 0, undef);
    $controller->render_static_page(2, 1);
    is_deeply $rendered, { template => "static_pages/help/$page" }, "$page renders its template";
    is_deeply $stashed, { basket_items => 2, show_basket_link => 1 }, "$page preserves basket stash";
    is $not_found, 0, "$page is not rejected";
}

for my $page (undef, '', 'audit-control-6f65b918', '../guidance', '%2e%2e%2fguidance') {
    $filepath = $page;
    ($rendered, $not_found, $stashed) = (undef, 0, undef);
    $controller->render_static_page(2, 1);
    my $label = defined $page ? "'$page'" : 'undefined';
    is $not_found, 1, "$label returns not found";
    ok !defined $rendered, "$label does not render a template";
    ok !defined $stashed, "$label does not set the basket stash";
}

done_testing();
